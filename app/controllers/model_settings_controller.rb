class ModelSettingsController < ApplicationController
  before_action :load_setting

  def show
  end

  def update
    if @model_setting.update(update_attributes)
      redirect_to model_setting_path, notice: "Model settings saved locally."
    else
      render :show, status: :unprocessable_entity
    end
  end

  def test_connection
    # Test unsaved form values without persisting them.
    @model_setting.assign_attributes(setting_params) if params[:model_setting]
    if @model_setting.valid?
      result = @model_setting.adapter.test_connection
      flash[result[:ok] ? :notice : :alert] = result[:message]
    else
      flash[:alert] = @model_setting.errors.full_messages.to_sentence
    end
    redirect_to model_setting_path
  end

  private

  def load_setting
    @model_setting = current_user.model_setting || current_user.build_model_setting
  end

  def setting_params
    params.require(:model_setting).permit(:provider_type, :base_url, :model_identifier, :api_key, :timeout_seconds)
  end

  def update_attributes
    attributes = setting_params
    submitted_key = attributes.delete(:api_key)
    remove_key = ActiveModel::Type::Boolean.new.cast(params.dig(:model_setting, :remove_api_key))

    # A blank password field must not erase an encrypted secret as a side effect
    # of changing an unrelated setting. Removal therefore requires its own
    # explicit checkbox.
    attributes[:api_key] = remove_key ? nil : submitted_key if remove_key || submitted_key.present?
    attributes
  end
end
